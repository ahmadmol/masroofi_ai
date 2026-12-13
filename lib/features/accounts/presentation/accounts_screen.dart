import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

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
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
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

/// شاشة «أموالي»: صافي الثروة + الحسابات + الديون والسلف + الميزانيات + الجمعيات.
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  static const _tabs = ['الحسابات', 'الديون والسلف', 'الميزانيات', 'الجمعيات'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsControllerProvider);
    final ledgerAsync = ref.watch(ledgerReadModelProvider);

    return DefaultTabController(
      length: _tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('أموالي والحسابات'),
          actions: [
            IconButton(
              onPressed: () => AccountEditorSheet.show(context),
              icon: const Icon(Icons.add_card_rounded),
              tooltip: 'إضافة حساب جديد',
            ),
            IconButton(
              onPressed: () => context.push('/settings'),
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'الإعدادات',
            ),
            const SizedBox(width: AppSpacing.s8),
          ],
        ),
        body: settingsAsync.when(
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
            data: (model) => _MoneyHubBody(settings: settings, model: model),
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
    final era = settings.preferredCurrencyEra;
    final controller = DefaultTabController.of(context);

    return NestedScrollView(
      headerSliverBuilder: (context, _) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s16,
              AppSpacing.s8,
              AppSpacing.s16,
              AppSpacing.s4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FadeSlideIn(
                  child: _NetWorthHero(
                    model: model,
                    masked: masked,
                    era: era,
                    onToggleMask: () => ref
                        .read(settingsControllerProvider.notifier)
                        .updateMaskAmountsOnDashboard(!masked),
                    onReviewAccounts: () => controller.animateTo(0),
                  ),
                ),
                const SizedBox(height: AppSpacing.s12),
                FadeSlideIn(
                  index: 1,
                  child: _ShortcutRow(
                    model: model,
                    onSelect: controller.animateTo,
                  ),
                ),
                const SizedBox(height: AppSpacing.s10),
                FadeSlideIn(index: 2, child: _CategoriesEntry(model: model)),
              ],
            ),
          ),
        ),
        SliverOverlapAbsorber(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
          sliver: SliverPersistentHeader(
            pinned: true,
            delegate: _PillTabBarDelegate(
              tabs: AccountsScreen._tabs,
              background: Theme.of(context).scaffoldBackgroundColor,
            ),
          ),
        ),
      ],
      body: TabBarView(
        children: [
          _AccountsTab(model: model, masked: masked, era: era),
          DebtsTabView(inNestedScroll: true, masked: masked, era: era),
          BudgetsAndObligationsTabView(
            inNestedScroll: true,
            masked: masked,
            era: era,
          ),
          SavingsCirclesTabView(inNestedScroll: true, masked: masked, era: era),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// البطاقة البطلة: صافي الثروة والنقد بين يديك
// -----------------------------------------------------------------------------

/// النقد بين يديك = مجموع أرصدة الحسابات النقدية النشطة (null إن كان أحدها غير محدد).
int? cashOnHandQirsh(LedgerReadModel model) {
  var sum = 0;
  for (final account in model.activeAccounts) {
    if (account.type != AccountType.cash) continue;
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
      (a) => a.type == AccountType.cash,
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
          painter: const HeroPatternPainter(gold: AppColors.goldLight),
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
                        'صافي ثروتك',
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
                    'غير مكتمل بعد',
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
                      ? 'في حسابات بدون رصيد افتتاحي، حدّدها لتكتمل الصورة.'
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
                      label: const Text('مراجعة الحسابات'),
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
                            label: 'النقد بين يديك',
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
                            label: 'لي عند الناس',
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
                            label: 'عليّ للناس',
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

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({required this.model, required this.onSelect});

  final LedgerReadModel model;
  final ValueChanged<int> onSelect;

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

    final items = [
      (
        Icons.account_balance_wallet_rounded,
        theme.colorScheme.primary,
        'الحسابات',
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
      (
        Icons.handshake_rounded,
        f.transfer,
        'الديون والسلف',
        openDebts == 0 ? 'ولا دين' : '$openDebts مفتوحة',
      ),
      (
        Icons.donut_large_rounded,
        f.warning,
        'الميزانيات',
        limit == 0 ? 'غير محددة' : '${(spent * 100 / limit).round()}% مصروف',
      ),
      (Icons.groups_rounded, f.gold, 'الجمعيات', 'ادخار بالدور'),
    ];

    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: AppCard(
              padding: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: AppSpacing.s10,
              ),
              borderRadius: AppRadius.br16,
              onTap: () => onSelect(i),
              child: Column(
                children: [
                  AppIconTile(
                    icon: items[i].$1,
                    color: items[i].$2,
                    size: 38,
                    iconSize: 20,
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      items[i].$3,
                      maxLines: 1,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      items[i].$4,
                      maxLines: 1,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: f.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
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
          Icon(Icons.chevron_right_rounded, color: f.textFaint),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// شريط التبويبات الكبسولي المثبّت
// -----------------------------------------------------------------------------

class _PillTabBarDelegate extends SliverPersistentHeaderDelegate {
  const _PillTabBarDelegate({required this.tabs, required this.background});

  final List<String> tabs;
  final Color background;

  static const double _height = 60;

  @override
  double get minExtent => _height;

  @override
  double get maxExtent => _height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final theme = Theme.of(context);
    final f = context.finance;
    return ColoredBox(
      color: background,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s16,
          AppSpacing.s8,
          AppSpacing.s16,
          AppSpacing.s8,
        ),
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainer,
            borderRadius: AppRadius.brPill,
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerHeight: 0,
            indicatorSize: TabBarIndicatorSize.tab,
            splashBorderRadius: AppRadius.brPill,
            indicator: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: AppRadius.brPill,
              boxShadow: f.cardShadow,
            ),
            labelColor: theme.colorScheme.primary,
            unselectedLabelColor: f.textMuted,
            labelStyle: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            unselectedLabelStyle: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            labelPadding: const EdgeInsets.symmetric(horizontal: 16),
            tabs: [for (final t in tabs) Tab(height: 34, text: t)],
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _PillTabBarDelegate old) =>
      old.background != background || old.tabs != tabs;
}

// -----------------------------------------------------------------------------
// تبويب الحسابات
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
    final theme = Theme.of(context);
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
      AppSectionHeader(
        title: 'حساباتك',
        subtitle: active.isEmpty
            ? 'كاش، محافظ إلكترونية أو غيرها'
            : 'اضغط على الحساب لتعديله أو أرشفته',
        actionLabel: active.isEmpty ? null : 'إضافة',
        onAction: () => AccountEditorSheet.show(context),
      ),
      if (active.isEmpty)
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.s24),
          child: AppEmptyState(
            iconData: Icons.account_balance_wallet_outlined,
            title: 'لا توجد حسابات بعد',
            description:
                'أضف الكاش اللي معك أو محفظتك الإلكترونية لتتبع أموالك بدقة',
            actionLabel: 'إضافة حساب',
            onActionPressed: () => AccountEditorSheet.show(context),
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
      FadeSlideIn(
        index: active.length + 1,
        child: AppCard(
          backgroundColor: f.surfaceMint,
          borderColor: theme.colorScheme.primary.withValues(alpha: 0.25),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AppIconTile(
                    icon: Icons.add_card_rounded,
                    color: theme.colorScheme.primary,
                    size: 40,
                  ),
                  const SizedBox(width: AppSpacing.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'حساب جديد؟',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'اختر نوعاً جاهزاً أو أضف حساباً على كيفك',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: f.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s12),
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
              const SizedBox(height: AppSpacing.s12),
              AppButton.filled(
                isFullWidth: true,
                height: 48,
                icon: Icon(
                  Icons.add_rounded,
                  size: 20,
                  color: theme.colorScheme.onPrimary,
                ),
                label: 'إضافة حساب',
                onPressed: () => AccountEditorSheet.show(context),
              ),
            ],
          ),
        ),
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

    return MoneyHubTabScroll(
      inNestedScroll: true,
      storageKey: 'hub-accounts',
      children: children,
    );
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
    final subtitle = balance == null
        ? 'صافي الحركة ${masked ? '••••' : MoneyFormatter.format(amount: MoneyAmount.fromQirsh(movement), era: era, showSign: true, abbreviateCurrency: true)}'
        : account.type.displayName;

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
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            account.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (account.isPrimary) ...[
                          const SizedBox(width: 6),
                          const AppStatusBadge(
                            label: 'افتراضي',
                            tone: BadgeTone.gold,
                            icon: Icons.star_rounded,
                            dense: true,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: f.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: balance == null
                    ? const AppStatusBadge(
                        label: 'غير محدد',
                        tone: BadgeTone.warning,
                        icon: Icons.help_outline_rounded,
                      )
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: MaskableAmount(
                          qirsh: balance!,
                          masked: masked,
                          era: era,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: balance! < 0 ? f.expense : null,
                          ),
                        ),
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
          if (share != null) ...[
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
              'حدّد الرصيد الافتتاحي ليدخل الحساب بصافي ثروتك',
              style: theme.textTheme.labelSmall?.copyWith(color: f.warning),
            ),
          ],
        ],
      ),
    );
  }
}
