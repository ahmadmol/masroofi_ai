import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/route_names.dart';
import '../../../core/design_system/components/amount_text.dart';
import '../../../core/design_system/components/app_balance_card.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_error_state.dart';
import '../../../core/design_system/components/app_loading_state.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/components/masroofi_logo.dart';
import '../../../core/design_system/tokens/app_motion.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/ledger/ledger_projection.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/notifications/local_notification_service.dart';
import '../../../core/security/dashboard_visibility.dart';
import '../../settings/domain/app_settings.dart';
import '../../categories/presentation/category_icons.dart';
import '../../settings/presentation/notifications_sheet.dart';
import '../../settings/presentation/settings_controller.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../../transactions/presentation/day_details_screen.dart';
import '../../transactions/presentation/transaction_details_screen.dart';
import '../../transactions/presentation/transaction_editor_screen.dart';
import '../../voice_capture/presentation/voice_capture_sheet.dart';
import '../../widgets_sync/home_widget_sync.dart';

const _arabicMonths = [
  'كانون الثاني',
  'شباط',
  'آذار',
  'نيسان',
  'أيار',
  'حزيران',
  'تموز',
  'آب',
  'أيلول',
  'تشرين الأول',
  'تشرين الثاني',
  'كانون الأول',
];
const _arabicWeekdays = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];
const _shortWeekdays = ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'];

/// الشاشة الرئيسية: الرصيد، مصروف اليوم، الإدخال الصوتي، وآخر الحركات.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsControllerProvider);
    final ledgerAsync = ref.watch(ledgerReadModelProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: settingsAsync.when(
          loading: () => const AppLoadingState(),
          error: (err, _) => AppErrorState.readFailure(
            error: err,
            onRetry: () => ref.invalidate(settingsControllerProvider),
          ),
          data: (settings) => ledgerAsync.when(
            loading: () => const AppLoadingState(),
            error: (err, _) => AppErrorState.readFailure(
              error: err,
              onRetry: () => ref.invalidate(ledgerReadModelProvider),
            ),
            data: (model) => _DashboardBody(
              model: model,
              isMasked: settings.maskAmountsOnDashboard,
              onToggleMask: () async {
                final reveal = settings.maskAmountsOnDashboard;
                if (reveal && !await verifyDashboardFingerprint(context)) {
                  return;
                }
                if (!context.mounted) return;
                await ref
                    .read(settingsControllerProvider.notifier)
                    .updateMaskAmountsOnDashboard(!reveal);
              },
              weekStartsOn: settings.weekStartsOn,
              hasAi:
                  settings.hasAiKey ||
                  const String.fromEnvironment('GEMINI_API_KEY').isNotEmpty,
            ),
          ),
        ),
      ),
    );
  }
}

class _DashboardBody extends StatelessWidget {
  const _DashboardBody({
    required this.model,
    required this.isMasked,
    required this.onToggleMask,
    required this.hasAi,
    required this.weekStartsOn,
  });

  final LedgerReadModel model;
  final bool isMasked;
  final VoidCallback onToggleMask;
  final bool hasAi;
  final WeekStartDay weekStartsOn;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final startToday = DateTime(now.year, now.month, now.day);
    final endToday = DateTime(now.year, now.month, now.day + 1);
    final startMonth = DateTime(now.year, now.month);
    final endMonth = DateTime(now.year, now.month + 1);
    final weekOffset = (now.weekday - weekStartsOn.weekdayNumber) % 7;
    final startWeek = DateTime(now.year, now.month, now.day - weekOffset);
    final endWeek = DateTime(
      startWeek.year,
      startWeek.month,
      startWeek.day + 7,
    );
    final todayExpense = todayExpenseQirsh(model, now: now);
    final todayIncome = model.getIncomeInWindowQirsh(
      startToday.toUtc(),
      endToday.toUtc(),
    );
    final month = model.summarizeCashFlow(startMonth.toUtc(), endMonth.toUtc());
    final recent = model.activeTransactions.take(6).toList();
    final todayCount = model.getTransactionsForLocalDate(startToday).length;

    var i = 0;
    Widget item(Widget child) => FadeSlideIn(index: i++, child: child);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        item(_Header(now: now)),
        const SizedBox(height: AppSpacing.s12),
        item(
          AppBalanceCard(
            preferredCurrencyEra: CurrencyEra.newEra,
            totalKnownBalanceQirsh: model.getTotalKnownBalanceQirsh(),
            isMasked: isMasked,
            onToggleMask: onToggleMask,
            todayExpenseQirsh: todayExpense,
            monthIncomeQirsh: month.incomeQirsh,
            monthExpenseQirsh: month.expenseQirsh,
            onAddAccountTap: () => context.go(RouteNames.accounts),
          ),
        ),
        if (model.activeAccounts.any(
          (account) => account.currencyCode == 'USD',
        )) ...[
          const SizedBox(height: AppSpacing.s12),
          item(
            _DollarSummary(model: model, isMasked: isMasked, today: startToday),
          ),
        ],
        const SizedBox(height: AppSpacing.s16),
        item(_VoicePromptCard(hasAi: hasAi)),
        const SizedBox(height: AppSpacing.s16),
        item(const _QuickActions()),
        const SizedBox(height: AppSpacing.s20),
        item(
          _TodayStrip(
            expense: todayExpense,
            income: todayIncome,
            count: todayCount,
            isMasked: isMasked,
          ),
        ),
        const SizedBox(height: AppSpacing.s16),
        item(_WeekSpendCard(model: model, isMasked: isMasked, now: now)),
        const SizedBox(height: AppSpacing.s16),
        item(
          _TopCategoriesCard(
            model: model,
            isMasked: isMasked,
            from: startWeek,
            to: endWeek,
          ),
        ),
        const SizedBox(height: AppSpacing.s20),
        item(
          AppSectionHeader(
            title: 'آخر الحركات',
            subtitle: recent.isEmpty ? null : 'اضغط على أي حركة لعرض تفاصيلها',
            actionLabel: recent.isEmpty ? null : 'السجل الكامل',
            onAction: () => context.go(RouteNames.transactions),
          ),
        ),
        if (recent.isEmpty)
          item(const _EmptyRecent())
        else
          for (final tx in recent)
            item(
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                child: _TxTile(tx: tx, model: model, isMasked: isMasked),
              ),
            ),
      ],
    );
  }
}

class _DollarSummary extends StatelessWidget {
  const _DollarSummary({
    required this.model,
    required this.isMasked,
    required this.today,
  });

  final LedgerReadModel model;
  final bool isMasked;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final flow = model.summarizeCashFlow(
      today.toUtc(),
      tomorrow.toUtc(),
      currencyCode: 'USD',
    );
    final balance = model.getTotalKnownBalanceQirsh(currencyCode: 'USD');
    String amount(int? value) => isMasked
        ? '••••'
        : value == null
        ? 'غير محدد'
        : MoneyFormatter.format(
            amount: MoneyAmount.fromQirsh(value),
            era: CurrencyEra.usd,
          );

    return AppCard(
      child: Row(
        children: [
          for (final (label, value) in [
            ('رصيد الدولار', balance),
            ('دخل اليوم', flow.incomeQirsh),
            ('مصروف اليوم', flow.expenseQirsh),
          ])
            Expanded(
              child: Column(
                children: [
                  Text(label, style: Theme.of(context).textTheme.labelSmall),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(amount(value))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.now});
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final f = context.finance;
    final unread = ref.watch(unreadNotificationCountProvider);
    final hour = now.hour;
    final greeting = hour < 12
        ? 'صباح الخير'
        : hour < 18
        ? 'نهارك سعيد'
        : 'مساء الخير';
    final date =
        '${_arabicWeekdays[now.weekday - 1]}، ${now.day} ${_arabicMonths[now.month - 1]}';

    Widget action(
      IconData icon,
      String tip,
      VoidCallback onTap, {
      int badge = 0,
    }) {
      return Tooltip(
        message: tip,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.br16,
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: AppRadius.br16,
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(icon, size: 22),
                if (badge > 0)
                  PositionedDirectional(
                    top: 8,
                    end: 9,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: f.expense,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.colorScheme.surface,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        const MasroofiLogo(size: 46),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(greeting, style: theme.textTheme.titleLarge),
              Text(date, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        action(
          Icons.notifications_none_rounded,
          'الإشعارات',
          () => NotificationsSheet.show(context),
          badge: unread,
        ),
        const SizedBox(width: 8),
        action(
          Icons.settings_outlined,
          'الإعدادات',
          () => context.push(RouteNames.settings),
        ),
      ],
    );
  }
}

class _VoicePromptCard extends StatelessWidget {
  const _VoicePromptCard({required this.hasAi});
  final bool hasAi;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    return AppCard(
      onTap: () => showVoiceCaptureSheet(context),
      backgroundColor: f.surfaceMint,
      borderColor: theme.colorScheme.primary.withValues(alpha: 0.18),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          AppIconTile(
            icon: Icons.mic_none_rounded,
            color: theme.colorScheme.primary,
            size: 44,
            iconSize: 24,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'سجّل بصوتك',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: AppStatusBadge(
                        label: hasAi ? 'ذكاء اصطناعي' : 'باللهجة السورية',
                        tone: hasAi ? BadgeTone.gold : BadgeTone.brand,
                        icon: hasAi ? Icons.auto_awesome : null,
                        dense: true,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '«دفعت تكسي عشرين ألف وأكلت شاورما بعشرة»',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_left_rounded, color: theme.colorScheme.primary),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final f = context.finance;
    final theme = Theme.of(context);
    Widget tile(String label, IconData icon, Color color, VoidCallback onTap) {
      return Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.br20,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                AppIconTile(icon: icon, color: color, size: 44, iconSize: 23),
                const SizedBox(height: 6),
                Text(label, maxLines: 1, style: theme.textTheme.labelMedium),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tile(
          'مصروف',
          Icons.north_east_rounded,
          f.expense,
          () => TransactionEditorScreen.show(
            context,
            initialType: TransactionType.expense,
          ),
        ),
        tile(
          'دخل',
          Icons.south_west_rounded,
          f.income,
          () => TransactionEditorScreen.show(
            context,
            initialType: TransactionType.income,
          ),
        ),
        tile(
          'تحويل',
          Icons.swap_horiz_rounded,
          f.transfer,
          () => TransactionEditorScreen.show(
            context,
            initialType: TransactionType.transfer,
          ),
        ),
        tile(
          'بجملة',
          Icons.edit_note_rounded,
          f.gold,
          () => showVoiceCaptureSheet(context, startWithText: true),
        ),
      ],
    );
  }
}

class _TodayStrip extends StatelessWidget {
  const _TodayStrip({
    required this.expense,
    required this.income,
    required this.count,
    required this.isMasked,
  });

  final int expense;
  final int income;
  final int count;
  final bool isMasked;

  @override
  Widget build(BuildContext context) {
    final f = context.finance;
    final theme = Theme.of(context);
    Widget cell(String label, Widget value, IconData icon, Color color) =>
        Expanded(
          child: Row(
            children: [
              AppIconTile(icon: icon, color: color, size: 34, circle: true),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: theme.textTheme.labelSmall),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: value,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

    Widget money(int q, Color c) => isMasked
        ? Text('••••', style: theme.textTheme.titleSmall)
        : AmountText(
            amount: MoneyAmount.fromQirsh(q),
            abbreviateCurrency: true,
            style: theme.textTheme.titleSmall?.copyWith(
              color: c,
              fontWeight: FontWeight.w700,
            ),
          );

    return AppCard(
      onTap: () => DayDetailsScreen.show(context, DateTime.now()),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        children: [
          cell(
            'مصروف اليوم',
            money(expense, f.expense),
            Icons.north_east_rounded,
            f.expense,
          ),
          cell(
            'دخل اليوم',
            money(income, f.income),
            Icons.south_west_rounded,
            f.income,
          ),
          cell(
            'حركات اليوم',
            Text(
              '$count',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Icons.receipt_long_rounded,
            theme.colorScheme.primary,
          ),
        ],
      ),
    );
  }
}

class _WeekSpendCard extends StatelessWidget {
  const _WeekSpendCard({
    required this.model,
    required this.isMasked,
    required this.now,
  });

  final LedgerReadModel model;
  final bool isMasked;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final today = DateTime(now.year, now.month, now.day);
    final days = [
      for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i)),
    ];
    final values = [
      for (final d in days)
        model.getExpensesInWindowQirsh(
          d.toUtc(),
          d.add(const Duration(days: 1)).toUtc(),
        ),
    ];
    final maxV = values.fold<int>(0, math.max);
    final total = values.fold<int>(0, (a, b) => a + b);

    return AppCard(
      onTap: () => context.go(RouteNames.reports),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('إنفاق آخر 7 أيام', style: theme.textTheme.titleSmall),
                    Text(
                      'اضغط على يوم لعرض تفاصيله',
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
              if (!isMasked)
                AmountText(
                  amount: MoneyAmount.fromQirsh(total),
                  abbreviateCurrency: true,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 96,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: InkWell(
                      borderRadius: AppRadius.br12,
                      onTap: () => DayDetailsScreen.show(context, days[i]),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TweenAnimationBuilder<double>(
                            key: ValueKey(isMasked),
                            tween: Tween(
                              begin: 0,
                              end: isMasked || maxV == 0 ? 0 : values[i] / maxV,
                            ),
                            duration: AppMotion.of(context, AppMotion.chart),
                            curve: AppMotion.curveEnter,
                            builder: (context, v, _) => Container(
                              width: 13,
                              height: 4 + 62 * v,
                              decoration: BoxDecoration(
                                borderRadius: AppRadius.br8,
                                color: isMasked || values[i] == 0
                                    ? theme.colorScheme.outlineVariant
                                    : f.expense.withValues(
                                        alpha: i == 6 ? 1 : 0.62,
                                      ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _shortWeekdays[days[i].weekday - 1],
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: i == 6
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: i == 6 ? theme.colorScheme.primary : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TopCategoriesCard extends StatelessWidget {
  const _TopCategoriesCard({
    required this.model,
    required this.isMasked,
    required this.from,
    required this.to,
  });

  final LedgerReadModel model;
  final bool isMasked;
  final DateTime from;
  final DateTime to;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totals = <String, int>{};
    for (final t in model.activeTransactions) {
      if (!t.isExpense || t.currencyCode != 'SYP' || t.categoryId == null) {
        continue;
      }
      final at = t.occurredAtUtc.toLocal();
      if (at.isBefore(from) || !at.isBefore(to)) continue;
      totals[t.categoryId!] =
          (totals[t.categoryId!] ?? 0) + t.amountNewSypQirsh;
    }
    if (totals.isEmpty) return const SizedBox.shrink();
    final sum = totals.values.fold<int>(0, (a, b) => a + b);
    final top = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return AppCard(
      onTap: () => context.go(RouteNames.reports),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('وين راحت مصاريفك هالأسبوع؟', style: theme.textTheme.titleSmall),
          const SizedBox(height: 12),
          for (final e in top.take(4)) ...[
            Builder(
              builder: (context) {
                final cat = model.categories[e.key];
                final color = cat == null
                    ? theme.colorScheme.primary
                    : CategoryIcons.getColor(cat.colorToken, theme);
                final share = sum == 0 ? 0.0 : e.value / sum;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      AppIconTile(
                        icon: cat == null
                            ? Icons.category_rounded
                            : CategoryIcons.getIcon(cat.iconKey),
                        color: color,
                        size: 34,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    cat?.name ?? 'غير مصنف',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelLarge,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: AlignmentDirectional.centerEnd,
                                    child: Text(
                                      isMasked
                                          ? '${(share * 100).round()}%'
                                          : '${MoneyFormatter.format(amount: MoneyAmount.fromQirsh(e.value), abbreviateCurrency: true)} · ${(share * 100).round()}%',
                                      style: theme.textTheme.labelSmall,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            AppProgressBar(
                              value: share,
                              height: 6,
                              color: color,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _TxTile extends StatelessWidget {
  const _TxTile({
    required this.tx,
    required this.model,
    required this.isMasked,
  });

  final FinancialTransaction tx;
  final LedgerReadModel model;
  final bool isMasked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final cat = tx.categoryId != null ? model.categories[tx.categoryId] : null;
    final acc = model.accounts[tx.accountId];
    final (Color color, IconData fallback) = switch (tx.type) {
      TransactionType.expense => (f.expense, Icons.north_east_rounded),
      TransactionType.income => (f.income, Icons.south_west_rounded),
      TransactionType.transfer => (f.transfer, Icons.swap_horiz_rounded),
    };
    final iconColor = cat == null
        ? color
        : CategoryIcons.getColor(cat.colorToken, theme);
    final title = (tx.note?.trim().isNotEmpty ?? false)
        ? tx.note!.trim()
        : cat?.name ??
              (tx.type == TransactionType.transfer
                  ? 'تحويل داخلي'
                  : 'حركة مالية');
    final at = tx.occurredAtUtc.toLocal();
    final time =
        '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    final today = DateTime.now();
    final isToday =
        at.year == today.year && at.month == today.month && at.day == today.day;
    final when = isToday ? time : '${at.day}/${at.month} · $time';

    return AppCard(
      onTap: () => TransactionDetailsScreen.show(context, tx.id),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          AppIconTile(
            icon: cat != null ? CategoryIcons.getIcon(cat.iconKey) : fallback,
            color: iconColor,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    if (tx.source == TransactionSource.voice) ...[
                      const SizedBox(width: 4),
                      Icon(Icons.mic_rounded, size: 14, color: f.gold),
                    ],
                  ],
                ),
                Text(
                  [cat?.name, acc?.name, when]
                      .whereType<String>()
                      .where((s) => s.isNotEmpty && s != title)
                      .join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: isMasked
                  ? const Text('••••', semanticsLabel: 'المبلغ مخفي')
                  : AmountText(
                      amount: tx.type == TransactionType.expense
                          ? -tx.amount
                          : tx.amount,
                      era: tx.displayCurrency,
                      showSign: tx.type == TransactionType.income,
                      abbreviateCurrency: true,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyRecent extends StatelessWidget {
  const _EmptyRecent();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const AppIconTile(icon: Icons.receipt_long_rounded, size: 56),
          const SizedBox(height: 10),
          Text('لا توجد حركات بعد', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            'اضغط زر الميكروفون وقل مثلاً «اشتريت خبز بخمس تلاف»، أو أضف حركة يدوياً.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
