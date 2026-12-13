import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../app/router/route_names.dart';
import '../../../core/security/dashboard_visibility.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_empty_state.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_colors.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_shadows.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/design_system/tokens/app_typography.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ledger/ledger_projection.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../budgets/presentation/budgets_and_obligations_tab_view.dart';
import '../../categories/domain/category.dart';
import '../../categories/presentation/categories_screen.dart';
import '../../debts/presentation/debts_tab_view.dart';
import '../../savings_circles/presentation/savings_circles_tab_view.dart';
import '../../settings/domain/app_settings.dart';
import '../../settings/presentation/settings_controller.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/presentation/transaction_editor_screen.dart';
import '../data/event_sourced_accounts_repository.dart';
import '../domain/financial_account.dart';
import 'account_editor_sheet.dart';
import 'money_hub_widgets.dart';

enum MoneySection {
  accounts('الحسابات', 'wallets'),
  debts('الديون والسلف', 'debts'),
  budgets('الميزانيات', 'budgets'),
  circles('الجمعيات', 'circles');

  const MoneySection(this.title, this.path);
  final String title;
  final String path;
  String get location => '${RouteNames.accounts}/$path';
}

class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key, this.section});

  final MoneySection? section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsControllerProvider);
    final ledgerAsync = ref.watch(ledgerReadModelProvider);
    final canAdd = section == null || section == MoneySection.accounts;

    return Scaffold(
      appBar: AppBar(
        title: Text(section?.title ?? 'أموالي والحسابات'),
        actions: [
          if (section == null)
            IconButton(
              onPressed: () => context.push(RouteNames.settings),
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'الإعدادات',
            ),
          const SizedBox(width: AppSpacing.s8),
        ],
      ),
      floatingActionButton:
          canAdd && settingsAsync.hasValue && ledgerAsync.hasValue
          ? FloatingActionButton.extended(
              key: const ValueKey('add-account-fab'),
              heroTag: null,
              onPressed: () => AccountEditorSheet.show(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('إضافة حساب'),
            )
          : null,
      body: SafeArea(
        top: false,
        child: settingsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => AppErrorState.readFailure(
            error: err,
            onRetry: () => ref.invalidate(settingsControllerProvider),
          ),
          data: (settings) => ledgerAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => AppErrorState.readFailure(
              error: err,
              onRetry: () => ref.invalidate(ledgerReadModelProvider),
            ),
            data: (model) {
              final masked = settings.maskAmountsOnDashboard;
              final era = settings.preferredCurrencyEra == CurrencyEra.oldEra
                  ? CurrencyEra.oldEra
                  : CurrencyEra.newEra;
              return switch (section) {
                null => _MoneyHubBody(settings: settings, model: model),
                MoneySection.accounts => _AccountsTab(
                  model: model,
                  masked: masked,
                  era: era,
                ),
                MoneySection.debts => DebtsTabView(masked: masked, era: era),
                MoneySection.budgets => BudgetsAndObligationsTabView(
                  masked: masked,
                  era: era,
                ),
                MoneySection.circles => SavingsCirclesTabView(
                  masked: masked,
                  era: era,
                ),
              };
            },
          ),
        ),
      ),
    );
  }
}

class _MoneyHubBody extends ConsumerWidget {
  const _MoneyHubBody({required this.settings, required this.model});

  final AppSettings settings;
  final LedgerReadModel model;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final masked = settings.maskAmountsOnDashboard;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        FadeSlideIn(
          child: _NetWorthHero(
            model: model,
            masked: masked,
            era: settings.preferredCurrencyEra == CurrencyEra.oldEra
                ? CurrencyEra.oldEra
                : CurrencyEra.newEra,
            onToggleMask: () async {
              if (masked && !await verifyDashboardFingerprint(context)) return;
              if (!context.mounted) return;
              await ref
                  .read(settingsControllerProvider.notifier)
                  .updateMaskAmountsOnDashboard(!masked);
            },
            onReviewAccounts: () =>
                context.push(MoneySection.accounts.location),
          ),
        ),
        const SizedBox(height: AppSpacing.s16),
        FadeSlideIn(index: 1, child: _MoneySections(model: model)),
        const SizedBox(height: AppSpacing.s12),
        FadeSlideIn(index: 2, child: _CategoriesEntry(model: model)),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// البطاقة البطلة: صافي الثروة والنقد بين يديك
// -----------------------------------------------------------------------------

/// النقد بين يديك = مجموع أرصدة الحسابات النقدية النشطة بالليرة (null إن كان أحدها غير محدد).
int? cashOnHandQirsh(LedgerReadModel model) {
  var sum = 0;
  for (final account in model.activeAccounts) {
    if (account.type != AccountType.cash || account.currencyCode != 'SYP') {
      continue;
    }
    final balance = model.getAccountBalanceQirsh(account.id);
    if (balance == null) return null;
    sum += balance;
  }
  return sum;
}

class _NetWorthHero extends StatelessWidget {
  const _NetWorthHero({
    required this.model,
    required this.masked,
    required this.era,
    required this.onToggleMask,
    required this.onReviewAccounts,
  });

  final LedgerReadModel model;
  final bool masked;
  final CurrencyEra era;
  final VoidCallback onToggleMask;
  final VoidCallback onReviewAccounts;

  static const _onHero = AppColors.lightOnPrimary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final netWorth = model.getTotalNetWealthQirsh();
    final cash = cashOnHandQirsh(model);
    final hasCashAccount = model.activeAccounts.any(
      (a) => a.type == AccountType.cash && a.currencyCode == 'SYP',
    );
    final receivables = model.getTotalReceivablesRemainingQirsh();
    final payables = model.getTotalPayablesRemainingQirsh();
    final muted = _onHero.withValues(alpha: 0.78);

    return Container(
      decoration: BoxDecoration(
        gradient: f.heroGradient,
        borderRadius: AppRadius.br28,
        boxShadow: AppShadows.hero,
      ),
      child: ClipRRect(
        borderRadius: AppRadius.br28,
        child: CustomPaint(
          painter: const HeroPatternPainter(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AppColors.goldLight,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'صافي ثروتك بالليرة',
                        style: AppTypography.eyebrow.copyWith(
                          color: AppColors.goldLight,
                        ),
                      ),
                    ),
                    Tooltip(
                      message: masked ? 'إظهار المبالغ' : 'إخفاء المبالغ',
                      child: InkWell(
                        onTap: onToggleMask,
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: _onHero.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            masked
                                ? Icons.visibility_off_rounded
                                : Icons.visibility_rounded,
                            size: 18,
                            color: _onHero,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s6),
                if (netWorth == null)
                  Text(
                    'أكمل أرصدة البداية',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: _onHero,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                else
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: MaskableAmount(
                      qirsh: netWorth,
                      masked: masked,
                      era: era,
                      style: AppTypography.moneyHero.copyWith(color: _onHero),
                    ),
                  ),
                const SizedBox(height: 2),
                Text(
                  netWorth == null
                      ? 'أدخل الرصيد الافتتاحي لكل حساب بالليرة لعرض الصافي.'
                      : 'أرصدتك + اللي إلك عند الناس − اللي عليك',
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
                if (netWorth == null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.goldLight,
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: onReviewAccounts,
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      label: const Text('عرض الحسابات'),
                    ),
                  ),
                const SizedBox(height: AppSpacing.s16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _onHero.withValues(alpha: 0.08),
                    borderRadius: AppRadius.br16,
                    border: Border.all(color: _onHero.withValues(alpha: 0.12)),
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      children: [
                        Expanded(
                          child: _HeroStat(
                            label: 'النقد',
                            icon: Icons.payments_rounded,
                            accent: AppColors.goldLight,
                            qirsh: cash,
                            emptyLabel: hasCashAccount ? 'غير محدد' : 'لا يوجد',
                            masked: masked,
                            era: era,
                          ),
                        ),
                        _divider(),
                        Expanded(
                          child: _HeroStat(
                            label: 'لي',
                            icon: Icons.south_west_rounded,
                            accent: AppColors.mint,
                            qirsh: receivables,
                            masked: masked,
                            era: era,
                          ),
                        ),
                        _divider(),
                        Expanded(
                          child: _HeroStat(
                            label: 'عليّ',
                            icon: Icons.north_east_rounded,
                            accent: AppColors.darkExpense,
                            qirsh: payables,
                            masked: masked,
                            era: era,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _divider() => VerticalDivider(
    color: _onHero.withValues(alpha: 0.18),
    width: 14,
    thickness: 1,
  );
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.label,
    required this.icon,
    required this.accent,
    required this.qirsh,
    required this.masked,
    required this.era,
    this.emptyLabel = 'غير محدد',
  });

  final String label;
  final IconData icon;
  final Color accent;
  final int? qirsh;
  final bool masked;
  final CurrencyEra era;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const onHero = AppColors.lightOnPrimary;
    final style = AppTypography.moneyStat.copyWith(color: onHero, fontSize: 14);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 13, color: accent),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: onHero.withValues(alpha: 0.78),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: qirsh == null
              ? Text(emptyLabel, style: style)
              : MaskableAmount(
                  qirsh: qirsh!,
                  masked: masked,
                  era: era,
                  style: style,
                ),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// اختصارات الأقسام + إدارة التصنيفات
// -----------------------------------------------------------------------------

class _MoneySections extends StatelessWidget {
  const _MoneySections({required this.model});

  final LedgerReadModel model;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final accounts = model.activeAccounts.length;
    final openDebts = model.activeDebts.where((d) => !d.isFullySettled).length;

    final now = DateTime.now();
    var limit = 0;
    var spent = 0;
    for (final b in model.budgets.values) {
      if (b.archived || b.year != now.year || b.month != now.month) continue;
      limit += b.amountNewSypQirsh;
      spent +=
          model
              .getBudgetProgress(b.categoryId, now.year, now.month)
              ?.spentAmountNewSypQirsh ??
          0;
    }

    final themeData = <MoneySection, (IconData, Color, String)>{
      MoneySection.accounts: (
        Icons.account_balance_wallet_rounded,
        theme.colorScheme.primary,
        accounts == 0
            ? 'أضف حساباً'
            : arabicCount(
                accounts,
                one: 'حساب واحد',
                two: 'حسابان',
                few: 'حسابات',
                many: 'حساباً',
              ),
      ),
      MoneySection.debts: (
        Icons.handshake_rounded,
        f.transfer,
        openDebts == 0 ? 'لا ديون مفتوحة' : '$openDebts مفتوحة',
      ),
      MoneySection.budgets: (
        Icons.donut_large_rounded,
        f.warning,
        limit == 0 ? 'حدّد ميزانية' : '${(spent * 100 / limit).round()}% مصروف',
      ),
      MoneySection.circles: (Icons.groups_rounded, f.gold, 'ادخار بالدور'),
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 720
            ? 4
            : constraints.maxWidth < 276 ||
                  MediaQuery.textScalerOf(context).scale(14) > 19
            ? 1
            : 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final section in MoneySection.values)
              SizedBox(
                width: (constraints.maxWidth - (columns - 1) * 10) / columns,
                child: AppCard(
                  key: ValueKey('money-${section.name}'),
                  padding: const EdgeInsets.all(12),
                  onTap: () => context.push(section.location),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AppIconTile(
                            icon: themeData[section]!.$1,
                            color: themeData[section]!.$2,
                            size: 36,
                            iconSize: 20,
                          ),
                          const Spacer(),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 14,
                            color: f.textFaint,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        section.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        themeData[section]!.$3,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _CategoriesEntry extends StatelessWidget {
  const _CategoriesEntry({required this.model});

  final LedgerReadModel model;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final expense = model.getActiveCategories(CategoryKind.expense).length;
    final income = model.getActiveCategories(CategoryKind.income).length;
    return AppCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s12,
        vertical: AppSpacing.s10,
      ),
      borderRadius: AppRadius.br16,
      onTap: () => CategoriesScreen.show(context),
      child: Row(
        children: [
          AppIconTile(
            icon: Icons.category_rounded,
            color: theme.colorScheme.primary,
            size: 36,
          ),
          const SizedBox(width: AppSpacing.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'إدارة التصنيفات',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '$expense للمصاريف · $income للدخل',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: f.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.arrow_forward_ios_rounded, size: 16, color: f.textFaint),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
class _AccountsTab extends ConsumerWidget {
  const _AccountsTab({
    required this.model,
    required this.masked,
    required this.era,
  });

  final LedgerReadModel model;
  final bool masked;
  final CurrencyEra era;

  static const _presets = [
    ('كاش', AccountType.cash, Icons.payments_rounded),
    ('شام كاش', AccountType.wallet, Icons.account_balance_wallet_rounded),
    ('سيريتل كاش', AccountType.wallet, Icons.account_balance_wallet_rounded),
    ('MTN كاش', AccountType.wallet, Icons.account_balance_wallet_rounded),
    ('حساب بنكي', AccountType.other, Icons.account_balance_rounded),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = context.finance;
    final active = model.activeAccounts;
    final archived = model.accounts.values.where((a) => a.archived).toList();
    final balances = {
      for (final a in active) a.id: model.getAccountBalanceQirsh(a.id),
    };
    final positiveTotals = <String, int>{};
    for (final account in active) {
      final balance = balances[account.id] ?? 0;
      if (balance <= 0) continue;
      positiveTotals[account.currencyCode] =
          (positiveTotals[account.currencyCode] ?? 0) + balance;
    }

    final children = <Widget>[
      if (active.isNotEmpty)
        const AppSectionHeader(
          title: 'حساباتك',
          subtitle: 'اضغط على الحساب لتعديله أو أرشفته',
        ),
      if (active.isEmpty)
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.s24),
          child: AppEmptyState(
            iconData: Icons.account_balance_wallet_outlined,
            title: 'لا توجد حسابات بعد',
            description:
                'أضف الكاش اللي معك أو محفظتك الإلكترونية لتتبع أموالك بدقة',
          ),
        )
      else
        for (var i = 0; i < active.length; i++)
          FadeSlideIn(
            index: i,
            child: _AccountCard(
              account: active[i],
              balance: balances[active[i].id],
              movement: model.getAccountNetMovementQirsh(active[i].id),
              share: (balances[active[i].id] ?? 0) > 0
                  ? balances[active[i].id]! /
                        positiveTotals[active[i].currencyCode]!
                  : null,
              masked: masked,
              era: active[i].currencyCode == 'USD' ? CurrencyEra.usd : era,
              onSetPrimary: active[i].isPrimary
                  ? null
                  : () => _setPrimary(context, ref, active[i]),
            ),
          ),
      const SizedBox(height: AppSpacing.s8),
      const AppSectionHeader(title: 'إضافة سريعة'),
      Wrap(
        spacing: AppSpacing.s8,
        runSpacing: AppSpacing.s8,
        children: [
          for (final p in _presets)
            ActionChip(
              avatar: Icon(p.$3, size: 16),
              label: Text(p.$1),
              shape: const StadiumBorder(),
              onPressed: () => AccountEditorSheet.show(
                context,
                presetName: p.$1,
                presetType: p.$2,
              ),
            ),
        ],
      ),
      if (active.length >= 2) ...[
        const SizedBox(height: AppSpacing.s12),
        AppButton.outlined(
          isFullWidth: true,
          height: 48,
          icon: const Icon(Icons.swap_horiz_rounded, size: 20),
          label: 'تحويل بين حساباتك',
          onPressed: () => TransactionEditorScreen.show(
            context,
            initialType: TransactionType.transfer,
          ),
        ),
      ],
      if (archived.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.s20),
        AppCard(
          padding: EdgeInsets.zero,
          child: Material(
            type: MaterialType.transparency,
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              leading: AppIconTile(
                icon: Icons.inventory_2_outlined,
                color: f.textMuted,
                size: 36,
              ),
              title: const Text('الحسابات المؤرشفة'),
              subtitle: Text('${archived.length} مخفية من الإجمالي'),
              children: [
                for (final account in archived)
                  ListTile(
                    leading: Icon(
                      AccountEditorSheet.iconFor(account.type),
                      color: f.textMuted,
                    ),
                    title: Text(account.name),
                    trailing: TextButton(
                      onPressed: () => _restore(context, ref, account),
                      child: const Text('استعادة'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    ];

    return MoneyHubTabScroll(storageKey: 'hub-accounts', children: children);
  }

  Future<void> _setPrimary(
    BuildContext context,
    WidgetRef ref,
    FinancialAccount account,
  ) async {
    try {
      await ref
          .read(accountsRepositoryProvider)
          .setDefaultAccount(
            account.id,
            idempotencyKey:
                'form:acc_default:${account.id}:${const Uuid().v4()}',
          );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('صار «${account.name}» الحساب الافتراضي')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            FailureMessages.forUser(
              error,
              fallback: 'تعذّر تعيين الحساب الافتراضي. حاول مجدداً.',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _restore(
    BuildContext context,
    WidgetRef ref,
    FinancialAccount account,
  ) async {
    try {
      await ref.read(accountsRepositoryProvider).restoreAccount(account.id);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            FailureMessages.forUser(
              error,
              fallback: 'تعذّرت استعادة الحساب. حدّث القائمة وحاول مجدداً.',
            ),
          ),
        ),
      );
    }
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.account,
    required this.balance,
    required this.movement,
    required this.share,
    required this.masked,
    required this.era,
    required this.onSetPrimary,
  });

  final FinancialAccount account;
  final int? balance;
  final int movement;
  final double? share;
  final bool masked;
  final CurrencyEra era;
  final VoidCallback? onSetPrimary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final tint = switch (account.type) {
      AccountType.cash => f.income,
      AccountType.wallet => f.transfer,
      AccountType.other => theme.colorScheme.primary,
    };
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.s10),
      onTap: () => AccountEditorSheet.show(context, initialAccount: account),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIconTile(
                icon: AccountEditorSheet.iconFor(account.type),
                color: tint,
                size: 46,
              ),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (account.name.trim() != account.type.displayName) ...[
                      const SizedBox(height: 2),
                      Text(
                        account.type.displayName,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: f.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'خيارات الحساب',
                icon: Icon(Icons.more_vert_rounded, color: f.textFaint),
                onSelected: (value) {
                  if (value == 'edit') {
                    AccountEditorSheet.show(context, initialAccount: account);
                  } else if (value == 'primary') {
                    onSetPrimary?.call();
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: Text('تعديل أو أرشفة'),
                  ),
                  if (onSetPrimary != null)
                    const PopupMenuItem(
                      value: 'primary',
                      child: Text('تعيينه كحساب افتراضي'),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s8),
          Wrap(
            spacing: AppSpacing.s8,
            runSpacing: AppSpacing.s8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (balance == null)
                    Text(
                      'صافي الحركة',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: f.textMuted,
                      ),
                    ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: MaskableAmount(
                      qirsh: balance ?? movement,
                      showSign: balance == null,
                      masked: masked,
                      era: era,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: !masked && (balance ?? movement) < 0
                            ? f.expense
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
              if (account.isPrimary)
                const AppStatusBadge(
                  label: 'افتراضي',
                  tone: BadgeTone.gold,
                  icon: Icons.star_rounded,
                  dense: true,
                ),
            ],
          ),
          if (share != null && !masked) ...[
            const SizedBox(height: AppSpacing.s12),
            Row(
              children: [
                Expanded(
                  child: AppProgressBar(value: share!, height: 6, color: tint),
                ),
                const SizedBox(width: AppSpacing.s8),
                Text(
                  '${(share! * 100).round()}% من رصيدك',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: f.textMuted,
                  ),
                ),
              ],
            ),
          ] else if (balance == null) ...[
            const SizedBox(height: AppSpacing.s8),
            Text(
              account.currencyCode == 'USD'
                  ? 'حدّد الرصيد الافتتاحي لعرض رصيد الحساب بالدولار'
                  : 'حدّد الرصيد الافتتاحي ليدخل الحساب بصافي ثروتك',
              style: theme.textTheme.labelSmall?.copyWith(color: f.warning),
            ),
          ],
        ],
      ),
    );
  }
}
